#!/bin/sh
# Renders values that worked with chart 0.x and would start an empty or unreachable grocy.
set -eu
cd "$(dirname "$0")/.."

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

# refused MESSAGE [helm arguments]
refused() {
	message=$1
	shift
	if out=$(helm template t . "$@" 2>&1); then
		fail "accepted: $*"
	fi
	case $out in *"$message"*) ;; *) fail "unexpected message for $*: $out" ;; esac
}

deployment() {
	helm template t . --show-only templates/deployment.yaml "$@"
}

refused "Values from chart 0.x" --set env.PUID=1000
refused "Values from chart 0.x" --set persistence.subPath=null
refused "does not read /config" --set 'extraVolumeMounts[0].name=own,extraVolumeMounts[0].mountPath=/config'
refused "does not read /config/data/storage" --set 'extraVolumeMounts[0].name=own,extraVolumeMounts[0].mountPath=/config/data/storage'
refused "set persistence.enabled to false" --set 'extraVolumeMounts[0].name=own,extraVolumeMounts[0].mountPath=/data'

own=$(deployment --set persistence.enabled=false \
	--set 'extraVolumeMounts[0].name=own,extraVolumeMounts[0].mountPath=/data,extraVolumeMounts[0].subPath=data' \
	--set 'extraVolumes[0].name=own,extraVolumes[0].hostPath.path=/srv')
[ "$(echo "$own" | grep -c 'mountPath: /data$')" = 1 ] || fail "an own volume at /data is mounted next to the chart's"

deployment --set readinessProbe.httpGet.path=/grocy/login | sed -n '/startupProbe:/,/port:/p' | grep -q 'path: /grocy/login' ||
	fail "the startup probe ignores the path of the readiness probe"

helm template t . --show-only templates/pvc.yaml --set 'commonAnnotations.helm\.sh/resource-policy=keep' |
	grep -c 'resource-policy' | grep -qx 1 || fail "the resource policy is rendered twice"

echo "all checks passed"
