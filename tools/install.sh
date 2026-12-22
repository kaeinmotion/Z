#!/bin/sh
set -eu

# The native package contains the compiler, exporter and platform linker wrapper.
if [ "$#" -ne 0 ]; then
    echo "usage: install.sh" >&2
    exit 2
fi
case "$(uname -s):$(uname -m)" in
    Darwin:arm64) platform=darwin; arch=arm64 ;;
    Linux:x86_64) platform=linux; arch=x64 ;;
    *) echo "z installer: supported targets are macOS ARM64 and Linux x86-64" >&2; exit 1 ;;
esac
prefix=${Z_INSTALL_PREFIX:-"$HOME/.local/share/z"}
bin_dir=${Z_BIN_DIR:-"$HOME/.local/bin"}
case "$prefix" in /*) ;; *) prefix=$PWD/$prefix ;; esac
case "$bin_dir" in /*) ;; *) bin_dir=$PWD/$bin_dir ;; esac
case "$prefix" in
    /|*/|*/.|*/..) echo "z installer: use a specific installation directory" >&2; exit 1 ;;
esac
if [ -L "$prefix" ] || { [ -e "$prefix" ] && {
    [ ! -d "$prefix" ] || [ ! -x "$prefix/driver-$arch" ] ||
    [ ! -f "$prefix/z_native.sh" ] || [ ! -x "$prefix/zdiagnostic" ];
}; }; then
    echo "z installer: refusing to replace an unrelated installation directory" >&2
    exit 1
fi
launcher="$bin_dir/z"
if [ -L "$launcher" ] || { [ -e "$launcher" ] && {
    [ ! -f "$launcher" ] || ! grep -Fq 'exec /bin/sh "$Z_NATIVE_HOME/z_native.sh" "$@"' "$launcher";
}; }; then
    echo "z installer: refusing to replace an unrelated launcher" >&2
    exit 1
fi
parent=$(dirname "$prefix")
mkdir -p "$parent"
backup="$parent/.z-backup.$$"
if [ -e "$backup" ] || [ -L "$backup" ]; then
    echo "z installer: backup path already exists" >&2
    exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/z-install.XXXXXX")
staged=$(mktemp -d "$parent/.z-stage.XXXXXX")
launcher_tmp=
cleanup_native() {
    rm -rf "$work" "$staged"
    if [ -n "$launcher_tmp" ]; then rm -f "$launcher_tmp"; fi
    if [ -e "$backup" ] && [ ! -e "$prefix" ]; then
        mv "$backup" "$prefix"
    fi
}
trap cleanup_native EXIT
trap 'exit 1' HUP INT TERM
complete_native() {
    [ -x "$staged/driver-$arch" ] && [ -x "$staged/zexport" ] && [ -x "$staged/zdiagnostic" ] &&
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
    cp "$source_root/.z-native/driver-$arch" "$source_root/.z-native/zexport" "$source_root/.z-native/zdiagnostic" "$staged/"
    cp "$source_root/tools/z_native.sh" "$source_root/tools/link_native.sh" "$staged/"
    cp -R "$source_root/stdlib" "$staged/"
    complete_native || { echo "z installer: native build is incomplete" >&2; exit 1; }
fi
mkdir -p "$bin_dir"
quoted_prefix=$(printf '%s' "$prefix" | sed "s/'/'\\\\''/g")
launcher_tmp=$(mktemp "$bin_dir/.z-launcher.XXXXXX")
cat > "$launcher_tmp" <<EOF
#!/bin/sh
Z_NATIVE_HOME='$quoted_prefix'
export Z_NATIVE_HOME
exec /bin/sh "\$Z_NATIVE_HOME/z_native.sh" "\$@"
EOF
chmod 755 "$launcher_tmp"
if [ -e "$prefix" ]; then
    mv "$prefix" "$backup"
fi
if ! mv "$staged" "$prefix"; then
    echo "z installer: activation failed" >&2
    exit 1
fi
if ! mv -f "$launcher_tmp" "$launcher"; then
    rm -rf "$prefix"
    echo "z installer: launcher activation failed" >&2
    exit 1
fi
launcher_tmp=
rm -rf "$backup"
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
