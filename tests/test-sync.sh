#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
target="${tmpdir}/project"
mkdir -p "${target}"

starters=(
    .dockerignore deployment/Dockerfile deployment/start-server.sh
    deployment/k8s/namespace.yaml deployment/k8s/deployment.yaml
    deployment/k8s/service.yaml deployment/k8s/ingress.yaml deployment/k8s/kustomization.yaml
)

bash "${repo_root}/bin/devenv" sync "${target}"
test ! -e "${target}/deployment/k8s/app-env.sealedsecret.yaml"
test ! -e "${target}/deployment/k8s/ghcr-secret.sealedsecret.yaml"
test ! -e "${target}/.devcontainer/docker-compose.usb.yml"
if grep -q 'docker-compose.usb.yml' "${target}/.devcontainer/devcontainer.json"; then
    echo "USB should not be enabled by default." >&2
    exit 1
fi
for name in "${starters[@]}"; do
    cmp "${repo_root}/template/${name}" "${target}/${name}"
    printf '\n# project customization\n' >>"${target}/${name}"
done
printf '\n# release customization\n' >>"${target}/.github/workflows/release.yaml"
printf '\n# terraform customization\n' >>"${target}/main.tf"
printf '\n# project metadata\n' >>"${target}/pyproject.toml"
printf '\n# outdated deployment documentation\n' >>"${target}/deployment/README.md"
printf '\n# project initialization\n' >>"${target}/.devcontainer/initializeCommand.sh"
printf '\n# project image customization\n' >>"${target}/.devcontainer/Dockerfile"
printf '# generated app secret\n' >"${target}/deployment/k8s/app-env.sealedsecret.yaml"
printf '# generated pull secret\n' >"${target}/deployment/k8s/ghcr-secret.sealedsecret.yaml"
sed -i 's|ghcr.io/change-me/change-me:initial|ghcr.io/example/app@sha256:1234|' \
    "${target}/deployment/k8s/deployment.yaml"
cp -R "${target}" "${tmpdir}/before"

bash "${repo_root}/bin/devenv" sync "${target}"
cmp "${repo_root}/template/deployment/README.md" "${target}/deployment/README.md"
for name in "${starters[@]}" deployment/k8s/app-env.sealedsecret.yaml \
    deployment/k8s/ghcr-secret.sealedsecret.yaml pyproject.toml main.tf .github/workflows/release.yaml \
    .devcontainer/initializeCommand.sh .devcontainer/Dockerfile; do
    cmp "${tmpdir}/before/${name}" "${target}/${name}"
done

rm "${target}/deployment/k8s/service.yaml"
bash "${repo_root}/bin/devenv" sync "${target}"
cmp "${repo_root}/template/deployment/k8s/service.yaml" "${target}/deployment/k8s/service.yaml"
cmp "${tmpdir}/before/deployment/k8s/deployment.yaml" "${target}/deployment/k8s/deployment.yaml"

bash "${repo_root}/bin/devenv" sync --usb "${target}"
cmp "${repo_root}/template/.devcontainer/docker-compose.usb.yml" "${target}/.devcontainer/docker-compose.usb.yml"
grep -q '"docker-compose.devcontainer.yml", "docker-compose.usb.yml"' "${target}/.devcontainer/devcontainer.json"
printf '\n# project USB customization\n' >>"${target}/.devcontainer/docker-compose.usb.yml"
cp "${target}/.devcontainer/docker-compose.usb.yml" "${tmpdir}/usb.yml"
bash "${repo_root}/bin/devenv" sync "${target}"
cmp "${tmpdir}/usb.yml" "${target}/.devcontainer/docker-compose.usb.yml"
grep -q '"docker-compose.devcontainer.yml", "docker-compose.usb.yml"' "${target}/.devcontainer/devcontainer.json"
bash "${repo_root}/bin/devenv" sync --usb "${target}"
cmp "${tmpdir}/usb.yml" "${target}/.devcontainer/docker-compose.usb.yml"
printf '# custom initializer without a managed marker\n' >"${target}/.devcontainer/initializeCommand.sh"
bash "${repo_root}/bin/devenv" sync "${target}" 2>"${tmpdir}/warning"
grep -q 'initializer is not managed; set HOST_SERIAL_GID' "${tmpdir}/warning"
grep -qx '# custom initializer without a managed marker' "${target}/.devcontainer/initializeCommand.sh"
rm "${target}/.devcontainer/docker-compose.usb.yml"
bash "${repo_root}/bin/devenv" sync "${target}"
if grep -q 'docker-compose.usb.yml' "${target}/.devcontainer/devcontainer.json"; then
    echo "Removing the USB override should disable it on sync." >&2
    exit 1
fi
echo "Sync seeds missing deployment examples and preserves existing project files."
echo "USB access is opt-in and survives sync until the override is removed."
