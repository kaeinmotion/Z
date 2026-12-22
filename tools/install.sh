#!/bin/sh
set -eu

compiler=zc
case "$#:${1:-}" in
    0:) ;;
    1:--from-z)
        compiler=zbootstrap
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
    if [ "$compiler" = zbootstrap ]; then
        [ -x "$staged/zexport" ] || return 1
    else
        [ -x "$staged/zc" ] || return 1
    fi
    [ -x "$staged/zbootstrap" ] &&
        [ -f "$staged/runtime/z_rt.h" ] && [ -f "$staged/runtime/z_host.h" ] &&
        [ -f "$staged/runtime/z_host.c" ] && [ -f "$staged/runtime/allocation.inc" ]
}

prebuilt=0
platform=
case $(uname -s) in
    Darwin) platform=darwin ;;
    Linux) platform=linux ;;
esac
arch=$(uname -m)
if [ "$compiler" = zc ] && [ -n "$platform" ] && command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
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
    if [ "$compiler" = zbootstrap ]; then
        make -C "$work/source" rebuild Z_STAGE0="$stage0"
        install -m 755 "$work/source/zexport" "$staged/zexport"
    else
        make -C "$work/source" zbootstrap Z_STAGE0=
        install -m 755 "$work/source/zc" "$staged/zc"
    fi
    install -m 755 "$work/source/zbootstrap" "$staged/zbootstrap"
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
exec "$prefix/$compiler" "\$@"
EOF
chmod 755 "$bin_dir/z"

printf 'Installed z at %s\n' "$prefix"
if [ "$compiler" = zbootstrap ]; then
    printf 'Verify with %s/z <file.z> --verify-only --json\n' "$bin_dir"
    printf 'Build with %s/z <file.z> <output.c> <program>\n' "$bin_dir"
else
    printf 'Run programs with %s/z <file.z> -o <program> --json\n' "$bin_dir"
fi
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
