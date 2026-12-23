#!/usr/bin/env bash
# Quick cluster health check. Exits non-zero if any required check fails.
# Intended for a laptop or a bastion with a current kubeconfig, not as a
# replacement for Prometheus alerts.

set -euo pipefail

ARGOCD_NS="${ARGOCD_NS:-argocd}"
fail=0

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "missing required command: $1" >&2
    exit 1
  fi
}

need kubectl

echo "== context =="
kubectl config current-context
kubectl cluster-info | head -n 2

echo
echo "== nodes =="
if ! kubectl get nodes -o wide; then
  echo "failed to list nodes" >&2
  fail=1
fi

not_ready="$(kubectl get nodes --no-headers 2>/dev/null | awk '$2 != "Ready" { print $1 }' || true)"
if [[ -n "${not_ready}" ]]; then
  echo "nodes not Ready:" >&2
  echo "${not_ready}" >&2
  fail=1
else
  echo "all nodes Ready"
fi

echo
echo "== coredns =="
if ! kubectl -n kube-system get deploy coredns; then
  echo "coredns deployment not found" >&2
  fail=1
else
  ready="$(kubectl -n kube-system get deploy coredns -o jsonpath='{.status.readyReplicas}')"
  ready="${ready:-0}"
  replicas="$(kubectl -n kube-system get deploy coredns -o jsonpath='{.spec.replicas}')"
  if [[ "${ready}" != "${replicas}" ]]; then
    echo "coredns ready=${ready} desired=${replicas}" >&2
    fail=1
  else
    echo "coredns ready=${ready}/${replicas}"
  fi
fi

echo
echo "== pending pods =="
pending="$(kubectl get pods -A --field-selector=status.phase=Pending --no-headers 2>/dev/null || true)"
if [[ -n "${pending}" ]]; then
  echo "${pending}"
  echo "pending pods present" >&2
  fail=1
else
  echo "no pending pods"
fi

echo
echo "== argocd applications =="
if kubectl get ns "${ARGOCD_NS}" >/dev/null 2>&1; then
  kubectl -n "${ARGOCD_NS}" get applications
  unsynced="$(kubectl -n "${ARGOCD_NS}" get applications -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.status.sync.status}{" "}{.status.health.status}{"\n"}{end}' | awk '$2 != "Synced" || $3 != "Healthy" { print }')"
  if [[ -n "${unsynced}" ]]; then
    echo "applications not Synced/Healthy:" >&2
    echo "${unsynced}" >&2
    fail=1
  else
    echo "all applications Synced and Healthy"
  fi
else
  echo "namespace ${ARGOCD_NS} not found; skip Argo CD checks"
fi

echo
if [[ "${fail}" -ne 0 ]]; then
  echo "health check failed" >&2
  exit 1
fi

echo "health check passed"
