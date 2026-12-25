#!/bin/sh
# Upgrades the last chart with the linuxserver image to this one in the current cluster and
# checks that grocy still has its data.
set -eu
cd "$(dirname "$0")/.."

from=0.1.0
release=grocy
ns=grocy-upgrade

in_pod() {
	kubectl exec -n "$ns" "deploy/$release" -- sh -c "$1"
}

# login PORT: leaves a session cookie in /tmp/jar. A refused login redirects to /login?invalid=true.
login() {
	target=$(in_pod "curl -sf -o /dev/null -c /tmp/jar -L http://localhost:$1/ &&
		curl -sf -o /dev/null -c /tmp/jar -w '%{redirect_url}' -d 'username=admin&password=admin' http://localhost:$1/login")
	case $target in '' | *invalid*) return 1 ;; esac
}

step() {
	echo "==> $*"
}

fail() {
	echo "FAIL: $*" >&2
	kubectl get pods -n "$ns" >&2 || true
	kubectl logs -n "$ns" "deploy/$release" --tail=40 >&2 || true
	exit 1
}

step "install chart $from and add a location"
helm install "$release" oci://ghcr.io/an0nfunc/charts/grocy --version "$from" \
	-n "$ns" --create-namespace --wait --timeout 5m >/dev/null
login 80 || fail "cannot log in to the old release"
in_pod "curl -sf -b /tmp/jar -H 'Content-Type: application/json' \
	-d '{\"name\":\"upgrade-test\"}' http://localhost/api/objects/locations" >/dev/null || fail "cannot add a location"

step "--reuse-values is refused"
if out=$(helm upgrade "$release" . -n "$ns" --reuse-values 2>&1); then
	fail "the upgrade accepted PUID and PGID"
fi
case $out in *"Values from chart 0.x"*) ;; *) fail "unexpected message: $out" ;; esac

step "upgrade to this chart"
# config.php of grocy 4.3.0 names a login class that grocy 4.7 renamed.
helm upgrade "$release" . -n "$ns" --wait --timeout 5m -f - >/dev/null <<'YAML' || fail "the upgrade did not finish"
env:
  GROCY_AUTH_CLASS: Grocy\Middleware\Auth\DefaultAuthMiddleware
YAML

login 8080 || fail "cannot log in after the upgrade"
in_pod "curl -sf -b /tmp/jar http://localhost:8080/api/objects/locations" | grep -q upgrade-test ||
	fail "the location is gone"
in_pod "test -s /data/backups/grocy-unknown.db" || fail "the old database was not saved"

step "uninstall keeps the volume"
helm uninstall "$release" -n "$ns" --wait >/dev/null
kubectl get pvc "$release" -n "$ns" >/dev/null || fail "the volume claim is gone"

step "new install"
kubectl delete namespace "$ns" --wait >/dev/null
helm install "$release" . -n "$ns" --create-namespace --wait --timeout 5m >/dev/null || fail "the new install did not start"
login 8080 || fail "cannot log in to the new install"

echo "all checks passed"
