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
for name in "${starters[@]}"; do
    cmp "${repo_root}/template/${name}" "${target}/${name}"
    printf '\n# project customization\n' >>"${target}/${name}"
done
printf '\n# release customization\n' >>"${target}/.github/workflows/release.yaml"
printf '\n# terraform customization\n' >>"${target}/main.tf"
printf '\n# project metadata\n' >>"${target}/pyproject.toml"
printf '\n# outdated deployment documentation\n' >>"${target}/deployment/README.md"
printf '# generated app secret\n' >"${target}/deployment/k8s/app-env.sealedsecret.yaml"
printf '# generated pull secret\n' >"${target}/deployment/k8s/ghcr-secret.sealedsecret.yaml"
sed -i 's|ghcr.io/change-me/change-me:initial|ghcr.io/example/app@sha256:1234|' \
    "${target}/deployment/k8s/deployment.yaml"
cp -R "${target}" "${tmpdir}/before"

bash "${repo_root}/bin/devenv" sync "${target}"
cmp "${repo_root}/template/deployment/README.md" "${target}/deployment/README.md"
for name in "${starters[@]}" deployment/k8s/app-env.sealedsecret.yaml \
    deployment/k8s/ghcr-secret.sealedsecret.yaml pyproject.toml main.tf .github/workflows/release.yaml; do
    cmp "${tmpdir}/before/${name}" "${target}/${name}"
done

rm "${target}/deployment/k8s/service.yaml"
bash "${repo_root}/bin/devenv" sync "${target}"
cmp "${repo_root}/template/deployment/k8s/service.yaml" "${target}/deployment/k8s/service.yaml"
cmp "${tmpdir}/before/deployment/k8s/deployment.yaml" "${target}/deployment/k8s/deployment.yaml"
echo "Sync seeds missing deployment examples and preserves existing project files."
