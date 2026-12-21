#!/bin/sh
set -eu

repo=${Z_REPOSITORY:-https://github.com/kaeinmotion/Z.git}
prefix=${Z_INSTALL_PREFIX:-"${HOME}/.local/share/z"}
bin_dir=${Z_BIN_DIR:-"${HOME}/.local/bin"}
work=$(mktemp -d "${TMPDIR:-/tmp}/z-install.XXXXXX")

cleanup() {
    rm -rf "$work"
}
trap cleanup EXIT HUP INT TERM

for command in git make clang; do
    if ! command -v "$command" >/dev/null 2>&1; then
        printf 'z installer: required command not found: %s\n' "$command" >&2
        exit 1
    fi
done

git clone --depth 1 "$repo" "$work/source"
make -C "$work/source"
mkdir -p "$prefix" "$bin_dir"
install -m 755 "$work/source/zc" "$prefix/zc"
rm -rf "$prefix/runtime"
cp -R "$work/source/runtime" "$prefix/runtime"

cat > "$bin_dir/z" <<EOF
#!/bin/sh
cd "$prefix" || exit
exec ./zc "\$@"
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
