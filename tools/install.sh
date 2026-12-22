#!/bin/sh
set -eu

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
    [ -x "$staged/zc" ] && [ -x "$staged/zbootstrap" ] &&
        [ -f "$staged/runtime/z_rt.h" ] && [ -f "$staged/runtime/z_host.h" ] &&
        [ -f "$staged/runtime/z_host.c" ]
}

prebuilt=0
platform=
case $(uname -s) in
    Darwin) platform=darwin ;;
    Linux) platform=linux ;;
esac
arch=$(uname -m)
if [ -n "$platform" ] && command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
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
            printf 'z installer: prebuilt release unavailable; required command not found: %s\n' "$command" >&2
            exit 1
        fi
    done

    git clone --depth 1 "$repo" "$work/source"
    make -C "$work/source" zbootstrap
    install -m 755 "$work/source/zc" "$staged/zc"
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
exec "$prefix/zc" "\$@"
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
