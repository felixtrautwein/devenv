#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
target="${tmpdir}/project"
mkdir -p "${target}" "${tmpdir}/bin" "${tmpdir}/home"
bash "${repo_root}/bin/devenv" sync --usb "${target}"

cat >"${tmpdir}/bin/docker" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat >"${tmpdir}/bin/id" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    -u) echo 1000 ;;
    -g) echo 1000 ;;
    -nG) echo "users docker" ;;
    *) exit 1 ;;
esac
EOF
cat >"${tmpdir}/bin/stat" <<'EOF'
#!/usr/bin/env bash
echo 999
EOF
cat >"${tmpdir}/bin/getent" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == group && "$2" == "${TEST_SERIAL_GROUP:-}" ]]; then
    echo "$2:x:42:"
else
    exit 2
fi
EOF
chmod +x "${tmpdir}/bin/"*
export PATH="${tmpdir}/bin:${PATH}" HOME="${tmpdir}/home" USER=tester
env_file="${target}/.devcontainer/.env"
printf 'DEVENV_SKIP_PULL=1\n' >"${env_file}"

export TEST_SERIAL_GROUP=dialout
bash "${target}/.devcontainer/initializeCommand.sh"
grep -qx 'HOST_SERIAL_GID=42' "${env_file}"
bash "${target}/.devcontainer/initializeCommand.sh"
[[ "$(grep -c '^HOST_SERIAL_GID=' "${env_file}")" == 1 ]]

sed -i 's/^HOST_SERIAL_GID=.*/HOST_SERIAL_GID=1234/' "${env_file}"
bash "${target}/.devcontainer/initializeCommand.sh"
grep -qx 'HOST_SERIAL_GID=1234' "${env_file}"

sed -i 's/^HOST_SERIAL_GID=.*/HOST_SERIAL_GID=/' "${env_file}"
export TEST_SERIAL_GROUP=uucp
bash "${target}/.devcontainer/initializeCommand.sh"
grep -qx 'HOST_SERIAL_GID=42' "${env_file}"

sed -i '/^HOST_SERIAL_GID=/d' "${env_file}"
export TEST_SERIAL_GROUP=none
bash "${target}/.devcontainer/initializeCommand.sh" 2>"${tmpdir}/warning"
grep -q 'No dialout or uucp group found' "${tmpdir}/warning"
if grep -q '^HOST_SERIAL_GID=' "${env_file}"; then
    echo "No serial group should have been written." >&2
    exit 1
fi

printf 'HOST_SERIAL_GID=invalid\n' >>"${env_file}"
if bash "${target}/.devcontainer/initializeCommand.sh" 2>"${tmpdir}/error"; then
    echo "Expected an invalid serial group ID to fail." >&2
    exit 1
fi
grep -q 'HOST_SERIAL_GID must be a numeric group ID' "${tmpdir}/error"
echo "USB initialization detects and preserves serial group IDs."
